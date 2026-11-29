/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   simple.c                                           :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: tisilva <tisilva@student.42lisboa.com>     +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/11/27 08:17:46 by tisilva           #+#    #+#             */
/*   Updated: 2026/11/29 21:19:47 by leomiran         ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "push_swap.h"

static unsigned int	find_min(t_stack *a)
{
	int				min;
	unsigned int	pos_min;
	unsigned int	position;

	min = a->value;
	pos_min = 0;
	position = 0;
	while (a)
	{
		if (min > a->value)
		{
			min = a->value;
			pos_min = position;
		}
		a = a->next;
		position++;
	}
	return (pos_min);
}

static void	min_to_top(t_data *data, unsigned int size)
{
	unsigned int	pos_min;

	pos_min = find_min(data->a);
	if (pos_min <= size / 2)
		while (pos_min-- > 0)
			rotate(data, &data->a, 'a');
	else
		while (pos_min++ < size)
			reverse_rotate(data, &data->a, 'a');
}

void	simple_algorithm(t_data *data)
{
	unsigned int	size;

	size = stacksize(data->a);
	if (size <= 5)
	{
		small_algorithm(data);
		return ;
	}
	while (!is_sorted(data->a))
	{
		min_to_top(data, size);
		if (!is_sorted(data->a))
		{
			size--;
			push(data, &data->a, &data->b, 'b');
		}
	}
	while (data->b)
		push(data, &data->b, &data->a, 'a');
}
