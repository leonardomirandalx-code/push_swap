/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   small.c                                            :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: leomiran <marvin@42.fr>                    +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/11/29 21:27:40 by leomiran          #+#    #+#             */
/*   Updated: 2026/11/29 21:27:42 by leomiran         ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "push_swap.h"

static void	sort_three(t_data *data)
{
	if ((data->a->value > data->a->next->value)
		&& (data->a->value > data->a->next->next->value))
		rotate(data, &data->a, 'a');
	if ((data->a->next->value > data->a->value)
		&& (data->a->next->value > data->a->next->next->value))
		reverse_rotate(data, &data->a, 'a');
	if (data->a->value > data->a->next->value)
		swap(data, &data->a, 'a');
}

static unsigned int	find_min_pos(t_stack *a)
{
	int				min;
	unsigned int	pos_min;
	unsigned int	position;

	min = a->value;
	pos_min = 0;
	position = 0;
	while (a)
	{
		if (a->value < min)
		{
			min = a->value;
			pos_min = position;
		}
		a = a->next;
		position++;
	}
	return (pos_min);
}

static void	push_min(t_data *data)
{
	unsigned int	pos;
	unsigned int	size;

	size = stacksize(data->a);
	pos = find_min_pos(data->a);
	if (pos <= size / 2)
		while (pos-- > 0)
			rotate(data, &data->a, 'a');
	else
		while (pos++ < size)
			reverse_rotate(data, &data->a, 'a');
	push(data, &data->a, &data->b, 'b');
}

void	small_algorithm(t_data *data)
{
	unsigned int	size;

	if (is_sorted(data->a))
		return ;
	size = stacksize(data->a);
	if (size == 2)
		swap(data, &data->a, 'a');
	if (size == 3)
		sort_three(data);
	if (size == 4 || size == 5)
	{
		while (stacksize(data->a) > 3)
			push_min(data);
		sort_three(data);
		while (data->b)
			push(data, &data->b, &data->a, 'a');
	}
}
