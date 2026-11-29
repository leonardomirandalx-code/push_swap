/* ************************************************************************** */
/*                                                                            */
/*                                                        :::      ::::::::   */
/*   disorder.c                                         :+:      :+:    :+:   */
/*                                                    +:+ +:+         +:+     */
/*   By: tisilva <tisilva@student.42lisboa.com>     +#+  +:+       +#+        */
/*                                                +#+#+#+#+#+   +#+           */
/*   Created: 2026/11/27 08:17:46 by tisilva           #+#    #+#             */
/*   Updated: 2026/11/27 08:36:08 by tisilva          ###   ########.fr       */
/*                                                                            */
/* ************************************************************************** */

#include "push_swap.h"

double	compute_disorder(t_stack *a)
{
	size_t	mistakes;
	size_t	total_pairs;
	t_stack	*temp;

	if (!a || !a->next)
		return (0);
	mistakes = 0;
	total_pairs = 0;
	while (a)
	{
		temp = a->next;
		while (temp)
		{
			if (a->value > temp->value)
				mistakes++;
			temp = temp->next;
			total_pairs++;
		}
		a = a->next;
	}
	return ((double)mistakes / total_pairs);
}
